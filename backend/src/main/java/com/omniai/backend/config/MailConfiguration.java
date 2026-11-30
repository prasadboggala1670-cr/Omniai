package com.omniai.backend.config;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.autoconfigure.condition.ConditionalOnMissingBean;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.mail.javamail.JavaMailSender;
import org.springframework.mail.javamail.JavaMailSenderImpl;

import java.util.Properties;

@Configuration
public class MailConfiguration {
    @Bean
    @ConditionalOnMissingBean(JavaMailSender.class)
    JavaMailSender javaMailSender(
            @Value("${spring.mail.host:localhost}") String host,
            @Value("${spring.mail.port:25}") int port,
            @Value("${spring.mail.username:}") String username,
            @Value("${spring.mail.password:}") String password,
            @Value("${spring.mail.properties.mail.smtp.auth:false}") boolean authentication,
            @Value("${spring.mail.properties.mail.smtp.starttls.enable:false}") boolean startTls
    ) {
        JavaMailSenderImpl mailSender = new JavaMailSenderImpl();
        mailSender.setHost(host);
        mailSender.setPort(port);
        mailSender.setDefaultEncoding("UTF-8");
        if (!username.isBlank()) {
            mailSender.setUsername(username);
        }
        if (!password.isBlank()) {
            mailSender.setPassword(password);
        }

        Properties mailProperties = mailSender.getJavaMailProperties();
        mailProperties.setProperty("mail.smtp.auth", Boolean.toString(authentication));
        mailProperties.setProperty("mail.smtp.starttls.enable", Boolean.toString(startTls));
        mailProperties.setProperty("mail.smtp.connectiontimeout", "5000");
        mailProperties.setProperty("mail.smtp.timeout", "5000");
        mailProperties.setProperty("mail.smtp.writetimeout", "5000");
        return mailSender;
    }
}
